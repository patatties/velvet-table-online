extends RefCounted
## Versie-informatie voor het hoofdmenu: v<semver>-dev+<korte git-hash>.

const VERSION := "0.1.0"

static func git_hash() -> String:
	# 1) gegenereerd bestand (gebruikt bij een export), 2) git zelf tijdens ontwikkeling
	if FileAccess.file_exists("res://build_info.json"):
		var data = JSON.parse_string(FileAccess.get_file_as_string("res://build_info.json"))
		if data is Dictionary and data.has("hash"):
			return str(data["hash"])
	var out: Array = []
	var dir := ProjectSettings.globalize_path("res://")
	if OS.execute("git", ["-C", dir, "rev-parse", "--short", "HEAD"], out) == 0 and out.size() > 0:
		return str(out[0]).strip_edges()
	return "onbekend"

static func version_string() -> String:
	return "v%s-dev+%s" % [VERSION, git_hash()]
