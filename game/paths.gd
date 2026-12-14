extends RefCounted
## Opslaglocaties. Windows: Documenten\My Games\Velvet Table\{config,saves,logs,cache}.
## Andere platforms: user://. Er wordt nooit naast de exe geschreven.

const GAME_TITLE := "Velvet Table"

static func base_dir() -> String:
	if OS.get_name() == "Windows":
		var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
		if docs != "":
			return docs.path_join("My Games").path_join(GAME_TITLE)
	return ProjectSettings.globalize_path("user://")

static func sub_dir(name: String) -> String:
	var d := base_dir().path_join(name)
	if not DirAccess.dir_exists_absolute(d):
		DirAccess.make_dir_recursive_absolute(d)
	return d

static func config_file() -> String:
	return sub_dir("config").path_join("settings.cfg")

static func logs_dir() -> String:
	return sub_dir("logs")

static func avatar_file() -> String:
	return sub_dir("config").path_join("avatar.cfg")
