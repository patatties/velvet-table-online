extends RefCounted
## Versie-informatie voor het hoofdmenu.
## Bron van waarheid: project.godot > application/config/version (semver).
## Release-build (gemaakt door tools/build.ps1, met build_info.json): `v0.1.0`.
## Ontwikkelbuild: `v0.1.0-dev+<korte git-hash>`.

static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.0.0"))

static func _info() -> Dictionary:
	if FileAccess.file_exists("res://build_info.json"):
		var data = JSON.parse_string(FileAccess.get_file_as_string("res://build_info.json"))
		if data is Dictionary:
			return data
	return {}

static func is_release() -> bool:
	return bool(_info().get("release", false))

static func git_hash() -> String:
	# 1) gegenereerd bestand (gebruikt bij een export), 2) git zelf tijdens ontwikkeling
	var info := _info()
	if info.has("hash"):
		return str(info["hash"])
	if OS.has_feature("editor"):
		var out: Array = []
		var dir := ProjectSettings.globalize_path("res://")
		if OS.execute("git", ["-C", dir, "rev-parse", "--short", "HEAD"], out) == 0 and out.size() > 0:
			return str(out[0]).strip_edges()
	return "onbekend"

static func format_version(ver: String, release: bool, hash: String) -> String:
	return "v%s" % ver if release else "v%s-dev+%s" % [ver, hash]

static func version_string() -> String:
	return format_version(version(), is_release(), git_hash())
