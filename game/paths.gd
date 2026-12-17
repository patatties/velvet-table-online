extends RefCounted
## Opslaglocaties. Windows: Documenten\My Games\Velvet Table\{config,saves,logs,cache}.
## Andere platforms: user://. Er wordt nooit naast de exe geschreven.
##
## Testruns (--test) en runs met --data-dir <map> of de omgevingsvariabele VT_DATA_DIR gebruiken een eigen map,
## zodat ze de echte instellingen, het personage en de logs van de speler niet aanraken of verdringen.
## Testmodus zonder --data-dir: %TEMP%\VelvetTable-test.

const GAME_TITLE := "Velvet Table"
const Session = preload("res://game/session.gd")

## Expliciet gezet (tests, scripts); leeg = niet gezet.
static var override_dir := ""

## De map die een testrun / --data-dir gebruikt, of "" voor de echte spelersmap.
static func data_dir_override() -> String:
	if override_dir != "":
		return override_dir
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--data-dir" and i + 1 < args.size() and args[i + 1] != "":
			return args[i + 1]
	var env := OS.get_environment("VT_DATA_DIR")
	if env != "":
		return env
	if Session.test_mode or args.has("--test"):
		return test_dir()
	return ""

static func test_dir() -> String:
	var t := OS.get_environment("TEMP")
	if t == "":
		t = OS.get_environment("TMPDIR")
	if t == "":
		t = "/tmp"
	return t.replace("\\", "/").path_join("VelvetTable-test")

static func real_dir() -> String:
	if OS.get_name() == "Windows":
		var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
		if docs != "":
			return docs.path_join("My Games").path_join(GAME_TITLE)
	return ProjectSettings.globalize_path("user://")

static func base_dir() -> String:
	var o := data_dir_override()
	if o != "":
		return o
	return real_dir()

static func sub_dir(name: String) -> String:
	var d := base_dir().path_join(name)
	if not DirAccess.dir_exists_absolute(d):
		DirAccess.make_dir_recursive_absolute(d)
	return d

static func config_file() -> String:
	return sub_dir("config").path_join("settings.cfg")

static func logs_dir() -> String:
	return sub_dir("logs")

## Testmodus: omgevingsvariabele VT_AVATAR_FILE wijst een ander bestand aan, zodat een test het eigen personage van de speler
## niet overschrijft.
static func avatar_file() -> String:
	var t := OS.get_environment("VT_AVATAR_FILE")
	if t != "":
		return t
	return sub_dir("config").path_join("avatar.cfg")

## Laurels, bezit en oefening (game/store/profile.gd). VT_PROFILE_FILE: ander bestand, zodat een test het echte profiel niet aanraakt.
static func profile_file() -> String:
	var t := OS.get_environment("VT_PROFILE_FILE")
	if t != "":
		return t
	return sub_dir("saves").path_join("profile.cfg")

## Personages met hun fichebalans (game/store/roster.gd). VT_ROSTER_FILE: ander bestand, zodat een test de echte balansen niet
## aanraakt. Alleen VT_AVATAR_FILE gezet (hulpjes die een los personage klaarzetten): "" = alleen dat personage, niets bewaren.
static func roster_file() -> String:
	var t := OS.get_environment("VT_ROSTER_FILE")
	if t != "" or OS.get_environment("VT_AVATAR_FILE") != "":
		return t
	return sub_dir("saves").path_join("characters.cfg")
