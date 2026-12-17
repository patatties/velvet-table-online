extends RefCounted
## Auto-update (AGENTS.md sectie 6). Alle logica staat hier als losse, testbare functies;
## UpdateManager draait check() en install() (of run()) in een achtergrond-thread.
##
## Werkwijze: checksums.txt van de nieuwste release lezen (daar staan de bestandsnamen met de versie in) -> semver
## vergelijken -> asset voor dit platform downloaden naar cache\update\ -> SHA-256 controleren tegen checksums.txt uit de
## vaste map van die release -> nieuwe exe klaarzetten als <exe>.new -> pas bij afsluiten of "Restart now" wisselen
## (draaiende exe wordt .old, .new komt op zijn plek).
## Nooit wisselen terwijl het spel doorspeelt: alle data zit in de exe en Godot opent die steeds opnieuw op naam. Het
## lopende spel leest dan op de oude posities in het nieuwe bestand (verkeerde geluiden, laadfouten; t/m v0.5.2).
## Geen internet = gewoon starten.
##
## De lijst komt van github.com en niet van api.github.com: de API staat zonder inlog maar 60 verzoeken per uur per
## internetaansluiting toe en geeft daarna 403. De API is alleen nog de terugval als de lijst niet lukt.

const REPO_URL := "https://github.com/patatties/velvet-table-online"
const LATEST_LIST := REPO_URL + "/releases/latest/download/checksums.txt"
const DOWNLOAD_BASE := REPO_URL + "/releases/download"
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

## Naam van een pakket ("VelvetTable-1.2.3-windows-x64.zip") -> {version, key}; iets anders -> {}.
static func parse_package_name(name: String) -> Dictionary:
	var re := RegEx.create_from_string("^VelvetTable-([0-9]+\\.[0-9]+\\.[0-9]+(?:-[0-9A-Za-z.]+)?)-(windows-x64|linux-x64)(\\.zip|\\.tar\\.gz)$")
	var m := re.search(name)
	if m == null or not asset_extensions(m.get_string(2)).has(m.get_string(3)):
		return {}
	return {"version": m.get_string(1), "key": m.get_string(2)}

## Leest uit checksums.txt van een release welke versie het is en welk pakket bij dit platform hoort.
## -> {} als er geen versie uit te halen is (geen pakketten, of pakketten van verschillende versies), anders hetzelfde
## als pick_asset; `name` is "" als er voor dit platform geen pakket is. De adressen wijzen naar de vaste map van die
## versie, niet naar "latest": komt er intussen een nieuwere release, dan blijven lijst en pakket bij elkaar horen.
static func pick_from_list(text: String, key: String, download_base: String) -> Dictionary:
	var sums := parse_checksums(text)
	var version := ""
	for n in sums:
		var p := parse_package_name(n)
		if p.is_empty():
			continue
		if version != "" and p["version"] != version:
			return {}
		version = p["version"]
	if version == "":
		return {}
	var dir := "%s/v%s/" % [download_base, version]
	var out := {"version": version, "name": "", "url": "", "size": 0, "checksums_url": dir + "checksums.txt"}
	for ext in asset_extensions(key):
		var n := "VelvetTable-%s-%s%s" % [version, key, ext]
		if out["name"] == "" and sums.has(n):
			out["name"] = n
			out["url"] = dir + n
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

const READY_TRIES := 3      # zo vaak probeert een start het klaarstaande bestand te plaatsen; daarna alleen nog bij afsluiten

## Gegevens van de klaarstaande update ({version, sha256, exe, tries}); de exe zelf staat als <exe>.new naast het spel,
## zodat het wisselen alleen uit hernoemen bestaat.
static func ready_file(cache_dir: String) -> String:
	return cache_dir + "_ready.json"

static func new_path(exe_path: String) -> String:
	return exe_path + ".new"

## Zet `new_file` klaar naast de exe en controleert de kopie. Blokkeert (achtergrond-thread). -> {ok, error}
static func place_ready(new_file: String, cfg: Dictionary, version: String) -> Dictionary:
	discard_ready(cfg)
	var want := file_sha256(new_file)
	if want == "":
		return {"ok": false, "error": "nieuwe exe ontbreekt"}
	var to := new_path(cfg["exe_path"])
	if DirAccess.copy_absolute(new_file, to) != OK or file_sha256(to) != want:
		DirAccess.remove_absolute(to)
		return {"ok": false, "error": "nieuwe exe klaarzetten mislukt (%s)" % to.get_file()}
	if OS.get_name() != "Windows":
		OS.execute("chmod", ["+x", to])
	if not _save_ready(cfg, {"version": version, "sha256": want, "exe": cfg["exe_path"], "tries": 0}):
		DirAccess.remove_absolute(to)
		return {"ok": false, "error": "gegevens van de update niet te bewaren"}
	return {"ok": true, "error": ""}

static func _save_ready(cfg: Dictionary, m: Dictionary) -> bool:
	var f := FileAccess.open(ready_file(cfg["cache_dir"]), FileAccess.WRITE)
	if f == null:
		return false
	var ok := f.store_string(JSON.stringify(m))
	f.close()
	return ok

## De klaarstaande update voor deze exe, of {}: niets, onleesbaar, van een andere exe, of niet nieuwer dan wat er draait.
static func read_ready(cfg: Dictionary) -> Dictionary:
	var p := ready_file(cfg["cache_dir"])
	if not FileAccess.file_exists(p) or not FileAccess.file_exists(new_path(cfg["exe_path"])):
		return {}
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(p)) != OK or not (j.data is Dictionary):
		return {}
	var m: Dictionary = j.data
	if str(m.get("exe", "")) != str(cfg["exe_path"]) or str(m.get("sha256", "")).length() != 64 or not is_newer(str(m.get("version", "")), cfg["current_version"]):
		return {}
	return m

## Klopt het klaarstaande bestand nog met de SHA-256 van toen het werd klaargezet?
static func check_ready(cfg: Dictionary, m: Dictionary) -> bool:
	return not m.is_empty() and file_sha256(new_path(cfg["exe_path"])) == str(m["sha256"])

static func discard_ready(cfg: Dictionary) -> void:
	for p in [ready_file(cfg["cache_dir"]), new_path(cfg["exe_path"])]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)

## Plaatst de klaarstaande update. Alleen vlak voor het afsluiten of herstarten aanroepen. `verify`: eerst de SHA-256
## opnieuw controleren (bij een volgende start; in dezelfde sessie is dat net gedaan).
## -> {state: "none"|"installed"|"error", code, version, message}. Na een fout staat de oude exe er nog.
static func apply_ready(cfg: Dictionary, verify: bool) -> Dictionary:
	var m := read_ready(cfg)
	var res := {"state": "none", "code": "", "version": str(m.get("version", "")), "message": ""}
	if m.is_empty():
		return res
	if verify and not check_ready(cfg, m):
		discard_ready(cfg)
		res["state"] = "error"
		res["code"] = "checksum_mismatch"
		res["message"] = "klaarstaande update v%s klopt niet meer (SHA-256); weggegooid" % m["version"]
		return res
	m["tries"] = int(m.get("tries", 0)) + 1
	_save_ready(cfg, m)
	var rep := swap_exe(cfg["exe_path"])
	if not rep["ok"]:
		res["state"] = "error"
		res["code"] = "replace"
		res["message"] = rep["error"]
		return res
	DirAccess.remove_absolute(ready_file(cfg["cache_dir"]))
	res["state"] = "installed"
	res["message"] = "update naar v%s geplaatst" % m["version"]
	return res

## Draaiende exe -> .old, klaarstaande .new -> exe. Alleen hernoemen binnen één map, dus er staat nooit een half bestand.
## -> {ok, error}. Bij falen staat de oude exe er weer.
static func swap_exe(exe_path: String) -> Dictionary:
	var fresh := new_path(exe_path)
	if not FileAccess.file_exists(fresh):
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
	if not _rename(exe_path, old):
		return {"ok": false, "error": "exe-map niet beschrijfbaar (%s); update niet toegepast" % exe_path.get_base_dir()}
	if not _rename(fresh, exe_path):
		if not _rename(old, exe_path):
			return {"ok": false, "error": "nieuwe exe plaatsen mislukt en de oude staat nog als %s" % old.get_file()}
		return {"ok": false, "error": "nieuwe exe plaatsen mislukt; oude hersteld"}
	return {"ok": true, "error": ""}

## Hernoemen; een virusscanner houdt een nieuw bestand soms heel even vast, dus een paar keer proberen.
static func _rename(from: String, to: String) -> bool:
	for k in 5:
		if DirAccess.rename_absolute(from, to) == OK:
			return true
		OS.delay_msec(60)
	return false

## Bij de start: .old van een vorige update opruimen (mislukken is niet erg). Ruimt ook reserve-namen op
## (`<exe>.old.<n>`, zie swap_exe). Geeft true als er niets meer over is. Vlak na "Restart now" draait het oude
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
## cfg: {list_url, download_base, api_url, current_version, platform, [check_timeout]}; zonder list_url alleen de API.
## -> {state: "uptodate"|"available"|"offline"|"error"|"unsupported", code, version, message, log: Array, pick: Dictionary,
##     http: int, retry_min: int}
## `code` is een korte vaste sleutel voor de UI (offline, busy, server, bad_reply, no_package, unsupported); `http` is de
## statuscode bij busy/server en `retry_min` het aantal minuten tot GitHub weer antwoordt (0 = onbekend); `pick` is voor install().
static func check(transport, cfg: Dictionary) -> Dictionary:
	var log: Array = []
	var res := _result(log)
	res["pick"] = {}
	var key: String = cfg.get("platform", "")
	if key == "":
		res["state"] = "unsupported"
		res["code"] = "unsupported"
		res["message"] = "platform zonder update-ondersteuning"
		log.append(res["message"])
		return res
	var cur: String = cfg["current_version"]
	var timeout := float(cfg.get("check_timeout", CHECK_TIMEOUT_S))
	log.append("controleren op updates (huidig v%s)" % cur)
	var fails: Array = []       # mislukte antwoorden van het transport
	var unreadable := false
	if str(cfg.get("list_url", "")) != "":
		var l: Dictionary = transport.get_text(cfg["list_url"], timeout)
		if l["ok"]:
			var p := pick_from_list(l["body"], key, cfg["download_base"])
			if not p.is_empty():
				return _judge(res, p["version"], p if p["name"] != "" else {}, cur, key)
			unreadable = true
			log.append("checksums.txt van de laatste release is onleesbaar; terugval op de API")
		else:
			fails.append(l)
			log.append("checksums.txt van de laatste release niet gelukt (%s); terugval op de API" % _why(l))
	if str(cfg.get("api_url", "")) != "" and not transport.cancelled:
		var r: Dictionary = transport.get_text(cfg["api_url"], timeout)
		if r["ok"]:
			var parsed = JSON.parse_string(r["body"])
			if parsed is Dictionary and not parse_semver(str(parsed.get("tag_name", ""))).is_empty():
				return _judge(res, str(parsed["tag_name"]).trim_prefix("v"), pick_asset(parsed, key), cur, key)
			unreadable = true
		else:
			fails.append(r)
			log.append("GitHub-API niet gelukt (%s)" % _why(r))
	# beide wegen mislukt: de meest bruikbare uitleg wint (bezig, onleesbaar, serverfout, geen verbinding)
	for f in fails:
		if f["code"] in BUSY_CODES:
			_set_http(res, f)
	if res["code"] == "" and unreadable:
		res["code"] = "bad_reply"
	for f in fails:
		if res["code"] == "" and f["code"] >= 300:
			_set_http(res, f)
	if res["code"] == "":
		res["state"] = "offline"
		res["code"] = "offline"
	var why := PackedStringArray()
	for f in fails:
		why.append(_why(f))
	if unreadable:
		why.append("onleesbaar antwoord")
	res["message"] = "update-controle niet gelukt: %s" % "; ".join(why)
	log.append(res["message"])
	return res

const BUSY_CODES := [403, 429]      # GitHub weigert tijdelijk: te veel verzoeken vanaf deze aansluiting

static func _result(log: Array) -> Dictionary:
	return {"state": "error", "code": "", "version": "", "message": "", "log": log, "http": 0, "retry_min": 0}

static func _why(r: Dictionary) -> String:
	var s := str(r["error"])
	if r["code"] > 0 and not s.contains(str(r["code"])):
		s += " (HTTP %d)" % r["code"]
	if int(r.get("retry_s", 0)) > 0:
		s += ", weer mogelijk over %d s" % r["retry_s"]
	return s

## Zet de code voor een antwoord met een foutstatus: "busy" (403/429) of "server".
static func _set_http(res: Dictionary, r: Dictionary) -> void:
	res["code"] = "busy" if r["code"] in BUSY_CODES else "server"
	res["http"] = int(r["code"])
	res["retry_min"] = maxi(res["retry_min"], ceili(int(r.get("retry_s", 0)) / 60.0))

## Vergelijkt de gevonden versie met de huidige en vult het resultaat van check(). `pick` {} = geen bruikbaar pakket.
static func _judge(res: Dictionary, version: String, pick: Dictionary, cur: String, key: String) -> Dictionary:
	if not is_newer(version, cur):
		res["state"] = "uptodate"
		res["version"] = cur
		res["message"] = "up-to-date (laatste release v%s)" % version
	elif pick.is_empty():
		res["code"] = "no_package"
		res["message"] = "release v%s heeft geen bruikbaar pakket voor %s (of checksums.txt ontbreekt)" % [version, key]
	else:
		res["state"] = "available"
		res["version"] = pick["version"]
		res["pick"] = pick
		res["log"].append("nieuwere versie %s gevonden: %s" % [pick["version"], pick["name"]])
		return res
	res["log"].append(res["message"])
	return res

## Stap 2: downloaden, SHA-256 controleren en klaarzetten (nooit zonder geslaagde controle). Blokkeert. Het lopende spel
## merkt er niets van: de exe wordt pas gewisseld met apply_ready().
## cfg: {cache_dir, exe_path, current_version}; pick komt uit check(). De transport houdt `bytes_done` bij voor een voortgangsbalk.
## -> {state: "ready"|"error", code, version, message, log}
static func install(transport, cfg: Dictionary, pick: Dictionary) -> Dictionary:
	var log: Array = []
	var res := _result(log)
	res["version"] = pick.get("version", "")
	var exe_path: String = cfg["exe_path"]
	if not can_write_dir(exe_path.get_base_dir()):
		res["code"] = "not_writable"
		res["message"] = "exe-map is niet beschrijfbaar (%s); update niet toegepast" % exe_path.get_base_dir()
		log.append(res["message"])
		return res
	var cache: String = cfg["cache_dir"]
	var m := read_ready(cfg)
	if m.get("version", "") == pick.get("version", "-") and check_ready(cfg, m):
		res["state"] = "ready"
		res["message"] = "v%s stond al klaar (SHA-256 opnieuw gecontroleerd)" % pick["version"]
		log.append(res["message"])
		return res
	_rm_tree(cache)
	DirAccess.make_dir_recursive_absolute(cache)
	var c: Dictionary = transport.get_text(pick["checksums_url"], CHECK_TIMEOUT_S * 3.0)
	if not c["ok"]:
		res["code"] = "checksums"
		if c["code"] in BUSY_CODES:
			_set_http(res, c)
		res["message"] = "checksums.txt ophalen mislukt: %s" % _why(c)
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
		if d["code"] in BUSY_CODES:
			_set_http(res, d)
		res["message"] = "download mislukt: %s" % _why(d)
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
	var rep := place_ready(new_exe, cfg, pick["version"])
	_rm_tree(cache)
	if not rep["ok"]:
		res["code"] = "replace"
		res["message"] = rep["error"]
		log.append(res["message"])
		return res
	res["state"] = "ready"
	res["message"] = "v%s staat klaar; wordt geplaatst bij afsluiten of herstarten" % pick["version"]
	log.append(res["message"])
	return res

## check + install in een keer (automatische update bij het starten). Blokkeert (bedoeld voor een thread).
## cfg: zie check() en install().
## -> {state: "uptodate"|"ready"|"offline"|"error"|"unsupported", code, version, message, log: Array}
static func run(transport, cfg: Dictionary) -> Dictionary:
	var c := check(transport, cfg)
	if c["state"] != "available":
		c.erase("pick")
		return c
	var res := install(transport, cfg, c["pick"])
	res["log"] = c["log"] + res["log"]
	return res
