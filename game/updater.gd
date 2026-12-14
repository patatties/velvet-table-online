extends RefCounted
## Auto-update (AGENTS.md sectie 6). Alle logica staat hier als losse, testbare functies;
## UpdateManager draait check() en install() (of run()) in een achtergrond-thread.
##
## Werkwijze: GitHub Releases API -> semver vergelijken -> asset voor dit platform downloaden naar
## cache\update\ -> SHA-256 controleren tegen checksums.txt van dezelfde release -> exe in-place
## vervangen (draaiende exe wordt .old, nieuwe komt op zijn plek). Geen internet = gewoon starten.

const RELEASES_API := "https://api.github.com/repos/patatties/velvet-table-online/releases/latest"
const CHECK_TIMEOUT_S := 3.0
const DOWNLOAD_IDLE_TIMEOUT_S := 20.0
const MAX_ASSET_BYTES := 1 << 31   # 2 GiB

# ------------------------------------------------------------------ semver

## "v1.2.3-beta.1+abc" -> [1, 2, 3, "beta.1"]; ongeldig -> [].
static func parse_semver(s: String) -> Array:
	var t := s.strip_edges()
	if t.begins_with("v") or t.begins_with("V"):
		t = t.substr(1)
	var plus := t.find("+")
	if plus >= 0:
		t = t.substr(0, plus)
	var pre := ""
	var dash := t.find("-")
	if dash >= 0:
		pre = t.substr(dash + 1)
		t = t.substr(0, dash)
	var parts := t.split(".")
	if parts.size() != 3:
		return []
	var nums: Array = []
	for p in parts:
		if p == "" or not p.is_valid_int() or int(p) < 0:
			return []
		nums.append(int(p))
	nums.append(pre)
	return nums

static func _cmp_pre(a: String, b: String) -> int:
	if a == b:
		return 0
	if a == "":
		return 1       # een release is nieuwer dan zijn pre-release
	if b == "":
		return -1
	var pa := a.split(".")
	var pb := b.split(".")
	for i in range(mini(pa.size(), pb.size())):
		var x: String = pa[i]
		var y: String = pb[i]
		if x == y:
			continue
		if x.is_valid_int() and y.is_valid_int():
			return -1 if int(x) < int(y) else 1
		if x.is_valid_int():
			return -1
		if y.is_valid_int():
			return 1
		return -1 if x < y else 1
	return -1 if pa.size() < pb.size() else (1 if pa.size() > pb.size() else 0)

## -1, 0 of 1. Ongeldige versies tellen als "gelijk" (nooit updaten op rommel).
static func compare(a: String, b: String) -> int:
	var x := parse_semver(a)
	var y := parse_semver(b)
	if x.is_empty() or y.is_empty():
		return 0
	for i in 3:
		if x[i] != y[i]:
			return -1 if x[i] < y[i] else 1
	return _cmp_pre(x[3], y[3])

static func is_newer(candidate: String, current: String) -> bool:
	return compare(candidate, current) > 0

# ------------------------------------------------------------------ release lezen

## Platformsleutel in asset-namen (VelvetTable-<versie>-<sleutel>.<ext>); "" = geen update-ondersteuning.
static func platform_key(os_name := "", arch := "") -> String:
	var o := os_name if os_name != "" else OS.get_name()
	var a := arch if arch != "" else Engine.get_architecture_name()
	if a != "x86_64":
		return ""
	match o:
		"Windows": return "windows-x64"
		"Linux", "X11": return "linux-x64"
	return ""

static func asset_extensions(key: String) -> Array:
	return [".zip"] if key.begins_with("windows") else [".tar.gz", ".zip"]

## Zoekt in de release-JSON het juiste pakket en checksums.txt.
## -> {} als er niets bruikbaars is, anders {version, name, url, size, checksums_url}
static func pick_asset(release: Dictionary, key: String) -> Dictionary:
	if key == "" or bool(release.get("draft", false)) or bool(release.get("prerelease", false)):
		return {}
	var tag := str(release.get("tag_name", ""))
	if parse_semver(tag).is_empty():
		return {}
	var out := {"version": tag.trim_prefix("v"), "name": "", "url": "", "size": 0, "checksums_url": ""}
	var assets = release.get("assets", [])
	if not (assets is Array):
		return {}
	for ext in asset_extensions(key):
		for a in assets:
			if not (a is Dictionary):
				continue
			var n := str(a.get("name", ""))
			if n.begins_with("VelvetTable-") and n.ends_with("-%s%s" % [key, ext]) and out["name"] == "":
				out["name"] = n
				out["url"] = str(a.get("browser_download_url", ""))
				out["size"] = int(a.get("size", 0))
	for a in assets:
		if a is Dictionary and str(a.get("name", "")) == "checksums.txt":
			out["checksums_url"] = str(a.get("browser_download_url", ""))
	if out["name"] == "" or out["url"] == "" or out["checksums_url"] == "":
		return {}
	return out

## checksums.txt ("<sha256>  <bestand>" of "<sha256> *<bestand>") -> {bestand: sha256 in kleine letters}
static func parse_checksums(text: String) -> Dictionary:
	var out := {}
	for raw in text.split("\n"):
		var line := raw.strip_edges()
		if line == "" or line.begins_with("#"):
			continue
		var sp := line.find(" ")
		if sp != 64:
			continue
		var h := line.substr(0, 64).to_lower()
		var ok := true
		for c in h:
			if not "0123456789abcdef".contains(c):
				ok = false
				break
		if not ok:
			continue
		var name := line.substr(65).strip_edges()
		if name.begins_with("*"):
			name = name.substr(1)
		if name != "":
			out[name] = h
	return out

static func file_sha256(path: String) -> String:
	return FileAccess.get_sha256(path)

# ------------------------------------------------------------------ installeren

## Haalt het uitvoerbare bestand uit het gedownloade pakket. -> pad (in dest_dir) of "".
static func extract_exe(archive: String, dest_dir: String, exe_basename: String) -> String:
	DirAccess.make_dir_recursive_absolute(dest_dir)
	if archive.ends_with(".zip"):
		var z := ZIPReader.new()
		if z.open(archive) != OK:
			return ""
		var pick := ""
		var fallback := ""
		for f in z.get_files():
			if f.ends_with("/"):
				continue
			var b: String = f.get_file()
			if b == exe_basename:
				pick = f
			elif b.ends_with(".exe") or b.ends_with(".x86_64"):
				fallback = f
		if pick == "":
			pick = fallback
		if pick == "":
			z.close()
			return ""
		var data := z.read_file(pick)
		z.close()
		if data.is_empty():
			return ""
		var out := dest_dir.path_join(pick.get_file())
		var fa := FileAccess.open(out, FileAccess.WRITE)
		if fa == null:
			return ""
		fa.store_buffer(data)
		fa.close()
		return out
	# .tar.gz (Linux): het systeem-tar gebruikt
	var sub := dest_dir.path_join("untar")
	DirAccess.make_dir_recursive_absolute(sub)
	var o: Array = []
	if OS.execute("tar", ["-xzf", archive, "-C", sub], o, true) != 0:
		return ""
	for f in DirAccess.get_files_at(sub):
		if f == exe_basename or f.ends_with(".x86_64"):
			return sub.path_join(f)
	return ""

## Draaiende exe -> .old, nieuwe neerzetten. -> {ok, error}. Bij falen blijft de oude exe staan.
static func replace_exe(new_file: String, exe_path: String) -> Dictionary:
	if not FileAccess.file_exists(new_file):
		return {"ok": false, "error": "nieuwe exe ontbreekt"}
	var old := exe_path + ".old"
	if FileAccess.file_exists(old):
		DirAccess.remove_absolute(old)
		if FileAccess.file_exists(old):
			# nog vergrendeld (vorig proces draait nog): opzij zetten als .old.<n>; cleanup_old ruimt hem later op
			var n := 1
			while FileAccess.file_exists("%s.%d" % [old, n]) and n < 100:
				n += 1
			if DirAccess.rename_absolute(old, "%s.%d" % [old, n]) != OK or FileAccess.file_exists(old):
				return {"ok": false, "error": "oude %s.old kan niet worden opgeruimd" % exe_path.get_file()}
	if DirAccess.rename_absolute(exe_path, old) != OK:
		return {"ok": false, "error": "exe-map niet beschrijfbaar (%s); update niet toegepast" % exe_path.get_base_dir()}
	if DirAccess.copy_absolute(new_file, exe_path) != OK or not FileAccess.file_exists(exe_path):
		DirAccess.remove_absolute(exe_path)
		DirAccess.rename_absolute(old, exe_path)
		return {"ok": false, "error": "nieuwe exe plaatsen mislukt; oude hersteld"}
	if FileAccess.get_sha256(exe_path) != FileAccess.get_sha256(new_file):
		DirAccess.remove_absolute(exe_path)
		DirAccess.rename_absolute(old, exe_path)
		return {"ok": false, "error": "controle na plaatsen mislukt; oude hersteld"}
	if OS.get_name() != "Windows":
		OS.execute("chmod", ["+x", exe_path])
	return {"ok": true, "error": ""}

## Bij de start: .old van een vorige update opruimen (mislukken is niet erg). Ruimt ook reserve-namen op
## (`<exe>.old.<n>`, zie replace_exe). Geeft true als er niets meer over is. Vlak na "Restart now" draait het oude
## proces soms nog even en is de .old vergrendeld: UpdateManager probeert het daarom kort na de start opnieuw.
static func cleanup_old(exe_path: String) -> bool:
	var clean := true
	for f in old_files(exe_path):
		DirAccess.remove_absolute(f)
		if FileAccess.file_exists(f):
			clean = false
	return clean

## Alle achtergebleven oude exe's naast `exe_path`: `<exe>.old` en `<exe>.old.<n>`.
static func old_files(exe_path: String) -> Array:
	var out: Array = []
	var dir := exe_path.get_base_dir()
	var base := exe_path.get_file() + ".old"
	if not DirAccess.dir_exists_absolute(dir):
		return out
	for f in DirAccess.get_files_at(dir):
		if f == base or (f.begins_with(base + ".") and f.substr(base.length() + 1).is_valid_int()):
			out.append(dir.path_join(f))
	return out

## Wachttijden (s na de start) waarop een vergrendelde .old opnieuw wordt opgeruimd.
const CLEANUP_RETRY := [1.5, 4.0, 10.0, 25.0, 60.0]

static func can_write_dir(dir: String) -> bool:
	var probe := dir.path_join(".vt_write_probe_%d" % OS.get_process_id())
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		return false
	f.close()
	DirAccess.remove_absolute(probe)
	return true

static func _rm_tree(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_rm_tree(dir.path_join(d))
	DirAccess.remove_absolute(dir)

# ------------------------------------------------------------------ hele flow

## Stap 1: alleen controleren (geen download). Blokkeert (bedoeld voor een thread).
## cfg: {api_url, current_version, platform, [check_timeout]}
## -> {state: "uptodate"|"available"|"offline"|"error"|"unsupported", code, version, message, log: Array, pick: Dictionary}
## `code` is een korte vaste sleutel voor de UI (offline, bad_reply, no_package, unsupported); `pick` is voor install().
static func check(transport, cfg: Dictionary) -> Dictionary:
	var log: Array = []
	var res := {"state": "error", "code": "", "version": "", "message": "", "log": log, "pick": {}}
	var key: String = cfg.get("platform", "")
	if key == "":
		res["state"] = "unsupported"
		res["code"] = "unsupported"
		res["message"] = "platform zonder update-ondersteuning"
		log.append(res["message"])
		return res
	var cur: String = cfg["current_version"]
	log.append("controleren op updates (huidig v%s)" % cur)
	var r: Dictionary = transport.get_text(cfg["api_url"], float(cfg.get("check_timeout", CHECK_TIMEOUT_S)))
	if not r["ok"]:
		res["state"] = "offline"
		res["code"] = "offline"
		res["message"] = "update-controle niet gelukt: %s" % r["error"]
		log.append(res["message"])
		return res
	var parsed = JSON.parse_string(r["body"])
	if not (parsed is Dictionary):
		res["code"] = "bad_reply"
		res["message"] = "update-controle: onleesbaar antwoord"
		log.append(res["message"])
		return res
	var tag := str(parsed.get("tag_name", ""))
	if not is_newer(tag, cur):
		res["state"] = "uptodate"
		res["version"] = cur
		res["message"] = "up-to-date (laatste release %s)" % tag
		log.append(res["message"])
		return res
	var pick := pick_asset(parsed, key)
	if pick.is_empty():
		res["code"] = "no_package"
		res["message"] = "release %s heeft geen bruikbaar pakket voor %s (of checksums.txt ontbreekt)" % [tag, key]
		log.append(res["message"])
		return res
	res["state"] = "available"
	res["version"] = pick["version"]
	res["pick"] = pick
	log.append("nieuwere versie %s gevonden: %s" % [pick["version"], pick["name"]])
	return res

## Stap 2: downloaden, SHA-256 controleren en installeren (nooit zonder geslaagde controle). Blokkeert.
## cfg: {cache_dir, exe_path}; pick komt uit check(). De transport houdt `bytes_done` bij voor een voortgangsbalk.
## -> {state: "installed"|"error", code, version, message, log}
static func install(transport, cfg: Dictionary, pick: Dictionary) -> Dictionary:
	var log: Array = []
	var res := {"state": "error", "code": "", "version": pick.get("version", ""), "message": "", "log": log}
	var exe_path: String = cfg["exe_path"]
	if not can_write_dir(exe_path.get_base_dir()):
		res["code"] = "not_writable"
		res["message"] = "exe-map is niet beschrijfbaar (%s); update niet toegepast" % exe_path.get_base_dir()
		log.append(res["message"])
		return res
	var cache: String = cfg["cache_dir"]
	_rm_tree(cache)
	DirAccess.make_dir_recursive_absolute(cache)
	var c: Dictionary = transport.get_text(pick["checksums_url"], CHECK_TIMEOUT_S * 3.0)
	if not c["ok"]:
		res["code"] = "checksums"
		res["message"] = "checksums.txt ophalen mislukt: %s" % c["error"]
		log.append(res["message"])
		return res
	var sums := parse_checksums(c["body"])
	var want: String = sums.get(pick["name"], "")
	if want == "":
		res["code"] = "no_checksum"
		res["message"] = "geen checksum voor %s in checksums.txt; niet installeren" % pick["name"]
		log.append(res["message"])
		return res
	var archive := cache.path_join(pick["name"])
	var d: Dictionary = transport.download(pick["url"], archive, DOWNLOAD_IDLE_TIMEOUT_S, MAX_ASSET_BYTES)
	if not d["ok"]:
		res["code"] = "download"
		res["message"] = "download mislukt: %s" % d["error"]
		log.append(res["message"])
		_rm_tree(cache)
		return res
	var got := file_sha256(archive)
	if got != want:
		res["code"] = "checksum_mismatch"
		res["message"] = "SHA-256 klopt niet (verwacht %s, kreeg %s); niet installeren" % [want, got]
		log.append(res["message"])
		_rm_tree(cache)
		return res
	log.append("SHA-256 gecontroleerd: %s" % got)
	var new_exe := extract_exe(archive, cache.path_join("new"), exe_path.get_file())
	if new_exe == "":
		res["code"] = "extract"
		res["message"] = "uitvoerbaar bestand niet gevonden in %s" % pick["name"]
		log.append(res["message"])
		_rm_tree(cache)
		return res
	var rep := replace_exe(new_exe, exe_path)
	_rm_tree(cache)
	if not rep["ok"]:
		res["code"] = "replace"
		res["message"] = rep["error"]
		log.append(res["message"])
		return res
	res["state"] = "installed"
	res["message"] = "update naar v%s geinstalleerd; herstart om te gebruiken" % pick["version"]
	log.append(res["message"])
	return res

## check + install in een keer (automatische update bij het starten). Blokkeert (bedoeld voor een thread).
## cfg: {api_url, current_version, platform, cache_dir, exe_path}
## -> {state: "uptodate"|"installed"|"offline"|"error"|"unsupported", code, version, message, log: Array}
static func run(transport, cfg: Dictionary) -> Dictionary:
	var c := check(transport, cfg)
	if c["state"] != "available":
		c.erase("pick")
		return c
	var res := install(transport, cfg, c["pick"])
	res["log"] = c["log"] + res["log"]
	return res
