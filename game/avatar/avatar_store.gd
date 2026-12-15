extends RefCounted
## Bewaart het eigen personage van de speler in Documenten\My Games\Velvet Table\config\avatar.cfg.
##   [avatar]   het Rocketbox-personage (ook het lichaam en de kleding onder een gemaakt gezicht)
##   [creator]  alleen bij een gemaakt gezicht: version + de velden van CreatorCatalog.PARAMS. Ontbreekt deze sectie (oude
##              profielen) of klopt hij niet, dan is het een gewoon Rocketbox-personage. Oudere versies slaan hem over.
##   [extras]   accessoires uit de store: plek = item-id (ItemCatalog). Alleen gevulde plekken; onbekend id = niets. De huisbril
##              staat zoals altijd als "bril" in [avatar] accessories.

const Paths = preload("res://game/paths.gd")
const GameLog = preload("res://game/game_log.gd")
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const CreatorCatalog = preload("res://game/avatar/creator_catalog.gd")
const ItemCatalog = preload("res://game/store/item_catalog.gd")

## Tijdens een sessie (en in tests) te overschrijven; null = uit bestand.
static var override = null

static func load_current(path := "") -> RefCounted:
	if override != null:
		return override
	var p := path if path != "" else Paths.avatar_file()
	var cfg := ConfigFile.new()
	if cfg.load(p) != OK:
		return AvatarAppearance.presets()[0]
	var d := {}
	for k in ["name", "model", "frame", "build", "skin", "face_shape", "eye_color", "hair_style", "hair_color", "facial_hair", "outfit", "outfit_color", "accessories", "voice"]:
		if cfg.has_section_key("avatar", k):
			d[k] = cfg.get_value("avatar", k)
	if typeof(d.get("accessories")) == TYPE_PACKED_STRING_ARRAY:
		d["accessories"] = Array(d["accessories"])
	if cfg.has_section("creator"):
		var f: Array = [cfg.get_value("creator", "version", 0)]
		for q in CreatorCatalog.PARAMS.slice(0, CreatorCatalog.fields_in(f[0])):      # oudere versies: clean() vult aan
			f.append(cfg.get_value("creator", q[0], -1))
		d["face"] = CreatorCatalog.clean(f)
		if d["face"].is_empty():
			GameLog.warn("gemaakt gezicht in avatar.cfg is ongeldig of van een nieuwere versie: Rocketbox-personage gebruikt")
	if cfg.has_section("extras"):
		var ex := {}
		for s in ItemCatalog.SLOTS:
			var id = cfg.get_value("extras", s, "")
			ex[s] = ItemCatalog.by_id(id).get("n", 0) if typeof(id) == TYPE_STRING else 0
		d["extras"] = ex
	return AvatarAppearance.from_dict(d)

static func save(app, path := "") -> bool:
	var p := path if path != "" else Paths.avatar_file()
	var cfg := ConfigFile.new()
	var d: Dictionary = app.to_dict()
	for k in d:
		if k != "face" and k != "extras":
			cfg.set_value("avatar", k, d[k])
	if app.has_face():
		cfg.set_value("creator", "version", app.face[0])
		for i in CreatorCatalog.PARAMS.size():
			cfg.set_value("creator", CreatorCatalog.PARAMS[i][0], app.face[i + 1])
	for s in ItemCatalog.SLOTS:
		if app.extras[s] != 0:
			cfg.set_value("extras", s, ItemCatalog.by_n(app.extras[s])["id"])
	var err := cfg.save(p)
	if err != OK:
		GameLog.warn("personage opslaan mislukt (%d)" % err)
	return err == OK
