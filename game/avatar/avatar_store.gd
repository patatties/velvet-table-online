extends RefCounted
## Bewaart het eigen personage van de speler in Documenten\My Games\Velvet Table\config\avatar.cfg.

const Paths = preload("res://game/paths.gd")
const GameLog = preload("res://game/game_log.gd")
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")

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
	return AvatarAppearance.from_dict(d)

static func save(app, path := "") -> bool:
	var p := path if path != "" else Paths.avatar_file()
	var cfg := ConfigFile.new()
	var d: Dictionary = app.to_dict()
	for k in d:
		cfg.set_value("avatar", k, d[k])
	var err := cfg.save(p)
	if err != OK:
		GameLog.warn("personage opslaan mislukt (%d)" % err)
	return err == OK
