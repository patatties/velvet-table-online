extends "case_base.gd"
## Updater: semver, checksums, asset-keuze, en end-to-end met een nep-release (bestanden of een lokale HTTP-server).
## Raakt nooit het echte GitHub.

const Updater = preload("res://game/updater.gd")
const BuildInfo = preload("res://game/build_info.gd")
const FileTransport = preload("res://tests/file_transport.gd")
const HttpTransport = preload("res://game/http_transport.gd")

const OLD_BYTES := "OUDE-EXE-INHOUD"
const NEW_BYTES := "NIEUWE-EXE-INHOUD-0123456789"

func test_semver_vergelijken() -> void:
	assert_eq(Updater.compare("0.1.0", "0.1.0"), 0)
	assert_eq(Updater.compare("v0.1.1", "0.1.0"), 1)
	assert_eq(Updater.compare("0.1.0", "0.2.0"), -1)
	assert_eq(Updater.compare("1.0.0", "0.99.99"), 1)
	assert_eq(Updater.compare("0.10.0", "0.9.0"), 1, "numeriek, niet als tekst")
	assert_eq(Updater.compare("1.0.0", "1.0.0-beta.1"), 1, "release is nieuwer dan pre-release")
	assert_eq(Updater.compare("1.0.0-beta.2", "1.0.0-beta.10"), -1)
	assert_eq(Updater.compare("1.0.0-alpha", "1.0.0-beta"), -1)
	assert_eq(Updater.compare("1.0.0+abc", "1.0.0"), 0, "build-metadata telt niet mee")
	assert_true(Updater.is_newer("v0.2.0", "0.1.0"))
	assert_true(not Updater.is_newer("v0.1.0", "0.1.0"))
	assert_true(not Updater.is_newer("rommel", "0.1.0"), "ongeldig tag nooit updaten")
	assert_true(Updater.parse_semver("1.2").is_empty())
	assert_true(Updater.parse_semver("1.x.3").is_empty())
	assert_eq(Updater.parse_semver("v1.2.3-rc.1+9"), [1, 2, 3, "rc.1"])

func test_checksums_parsen() -> void:
	var h1 := "a".repeat(64)
	var h2 := "0123456789abcdef".repeat(4)
	var txt := "# commentaar\n%s  VelvetTable-0.1.0-windows-x64.zip\r\n%s *VelvetTable-0.1.0-linux-x64.tar.gz\nkort  rommel.zip\n%s  \n%s  twofly.json\n" % [h1, h2.to_upper(), h1, h2]
	var d := Updater.parse_checksums(txt)
	assert_eq(d.size(), 3)
	assert_eq(d["VelvetTable-0.1.0-windows-x64.zip"], h1)
	assert_eq(d["VelvetTable-0.1.0-linux-x64.tar.gz"], h2, "hoofdletters naar kleine letters, sterretje weg")
	assert_true(not d.has("rommel.zip"))

func _release(tag: String, names: Array, with_sums := true) -> Dictionary:
	var assets: Array = []
	for n in names:
		assets.append({"name": n, "browser_download_url": "https://fake.invalid/dl/" + n, "size": 10})
	if with_sums:
		assets.append({"name": "checksums.txt", "browser_download_url": "https://fake.invalid/dl/checksums.txt", "size": 5})
	return {"tag_name": tag, "draft": false, "prerelease": false, "assets": assets}

func test_asset_keuze_per_platform() -> void:
	var rel := _release("v0.2.0", ["VelvetTable-0.2.0-windows-x64.zip", "VelvetTable-0.2.0-linux-x64.tar.gz", "twofly.json"])
	var w := Updater.pick_asset(rel, "windows-x64")
	assert_eq(w["name"], "VelvetTable-0.2.0-windows-x64.zip")
	assert_eq(w["version"], "0.2.0")
	assert_eq(w["checksums_url"], "https://fake.invalid/dl/checksums.txt")
	var l := Updater.pick_asset(rel, "linux-x64")
	assert_eq(l["name"], "VelvetTable-0.2.0-linux-x64.tar.gz")
	assert_true(Updater.pick_asset(rel, "").is_empty(), "onbekend platform")
	assert_true(Updater.pick_asset(_release("v0.2.0", ["VelvetTable-0.2.0-linux-x64.tar.gz"]), "windows-x64").is_empty(), "geen asset voor dit platform")
	assert_true(Updater.pick_asset(_release("v0.2.0", ["VelvetTable-0.2.0-windows-x64.zip"], false), "windows-x64").is_empty(), "zonder checksums.txt nooit installeren")
	var pre := _release("v0.2.0", ["VelvetTable-0.2.0-windows-x64.zip"])
	pre["prerelease"] = true
	assert_true(Updater.pick_asset(pre, "windows-x64").is_empty())
	assert_true(Updater.pick_asset(_release("nonsens", ["VelvetTable-0.2.0-windows-x64.zip"]), "windows-x64").is_empty())

func test_platformsleutel() -> void:
	assert_eq(Updater.platform_key("Windows", "x86_64"), "windows-x64")
	assert_eq(Updater.platform_key("Linux", "x86_64"), "linux-x64")
	assert_eq(Updater.platform_key("macOS", "arm64"), "")
	assert_eq(Updater.platform_key("Windows", "arm64"), "")

func test_versielabel() -> void:
	assert_eq(BuildInfo.format_version("0.1.0", true, "abc1234"), "v0.1.0")
	assert_eq(BuildInfo.format_version("0.1.0", false, "abc1234"), "v0.1.0-dev+abc1234")
	assert_eq(BuildInfo.version(), "0.10.0", "versie komt uit project.godot")

# ------------------------------------------------------------------ hulp voor end-to-end

func _tmp() -> String:
	var d := OS.get_temp_dir().path_join("vt_updater_test_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(d)
	return d

func _rm(dir: String) -> void:
	Updater._rm_tree(dir)

func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()

## Maakt een zip met "Velvet Table.exe" (NEW_BYTES). -> pad
func _make_zip(path: String, exe_name := "Velvet Table.exe") -> void:
	var z := ZIPPacker.new()
	assert_eq(z.open(path), OK)
	z.start_file(exe_name)
	z.write_file(NEW_BYTES.to_utf8_buffer())
	z.close_file()
	z.close()

func _cfg(tmp: String, api: String) -> Dictionary:
	return {"api_url": api, "current_version": "0.1.0", "platform": "windows-x64",
		"cache_dir": tmp.path_join("cache/update"), "exe_path": tmp.path_join("app/Velvet Table.exe")}

func test_end_to_end_met_nep_release() -> void:
	var tmp := _tmp()
	_write(tmp.path_join("app/Velvet Table.exe"), OLD_BYTES)
	var zip := tmp.path_join("srv/VelvetTable-0.2.0-windows-x64.zip")
	DirAccess.make_dir_recursive_absolute(zip.get_base_dir())
	_make_zip(zip)
	var sums := "%s  VelvetTable-0.2.0-windows-x64.zip\n" % FileAccess.get_sha256(zip)
	var tr := FileTransport.new()
	var rel := _release("v0.2.0", ["VelvetTable-0.2.0-windows-x64.zip", "VelvetTable-0.2.0-linux-x64.tar.gz"])
	tr.routes["https://fake.invalid/api"] = {"text": JSON.stringify(rel)}
	tr.routes["https://fake.invalid/dl/checksums.txt"] = {"text": sums}
	tr.routes["https://fake.invalid/dl/VelvetTable-0.2.0-windows-x64.zip"] = {"file": zip}
	var cfg := _cfg(tmp, "https://fake.invalid/api")
	var r := Updater.run(tr, cfg)
	assert_eq(r["state"], "ready", str(r["log"]))
	assert_eq(r["version"], "0.2.0")
	assert_eq(FileAccess.get_file_as_string(cfg["exe_path"]), OLD_BYTES, "het lopende spel houdt zijn eigen exe")
	assert_eq(Updater.apply_ready(cfg, false)["state"], "installed")
	assert_eq(FileAccess.get_file_as_string(cfg["exe_path"]), NEW_BYTES, "nieuwe exe staat op zijn plek")
	assert_eq(FileAccess.get_file_as_string(cfg["exe_path"] + ".old"), OLD_BYTES, "oude exe is .old")
	assert_true(not DirAccess.dir_exists_absolute(tmp.path_join("cache/update")), "cache opgeruimd")
	# volgende start: .old opruimen
	Updater.cleanup_old(cfg["exe_path"])
	assert_true(not FileAccess.file_exists(cfg["exe_path"] + ".old"))
	# nogmaals draaien met de nieuwe versie: up-to-date, niets downloaden
	cfg["current_version"] = "0.2.0"
	var tr2 := FileTransport.new()
	tr2.routes = tr.routes
	var r2 := Updater.run(tr2, cfg)
	assert_eq(r2["state"], "uptodate")
	assert_eq(tr2.requested.size(), 1, "alleen de API aangeroepen")
	_rm(tmp)

func test_verkeerde_checksum_wordt_niet_geinstalleerd() -> void:
	var tmp := _tmp()
	_write(tmp.path_join("app/Velvet Table.exe"), OLD_BYTES)
	var zip := tmp.path_join("srv/VelvetTable-0.2.0-windows-x64.zip")
	DirAccess.make_dir_recursive_absolute(zip.get_base_dir())
	_make_zip(zip)
	var tr := FileTransport.new()
	tr.routes["https://fake.invalid/api"] = {"text": JSON.stringify(_release("v0.2.0", ["VelvetTable-0.2.0-windows-x64.zip"]))}
	tr.routes["https://fake.invalid/dl/checksums.txt"] = {"text": "%s  VelvetTable-0.2.0-windows-x64.zip\n" % "0".repeat(64)}
	tr.routes["https://fake.invalid/dl/VelvetTable-0.2.0-windows-x64.zip"] = {"file": zip}
	var cfg := _cfg(tmp, "https://fake.invalid/api")
	var r := Updater.run(tr, cfg)
	assert_eq(r["state"], "error")
	assert_true(str(r["message"]).contains("SHA-256"), r["message"])
	assert_eq(FileAccess.get_file_as_string(cfg["exe_path"]), OLD_BYTES, "oude exe ongemoeid")
	assert_true(not FileAccess.file_exists(cfg["exe_path"] + ".old"))
	# checksum ontbreekt voor dit bestand
	tr.routes["https://fake.invalid/dl/checksums.txt"] = {"text": "%s  iets-anders.zip\n" % "1".repeat(64)}
	var r2 := Updater.run(tr, cfg)
	assert_eq(r2["state"], "error")
	assert_eq(FileAccess.get_file_as_string(cfg["exe_path"]), OLD_BYTES)
	_rm(tmp)

func test_offline_en_onbeschrijfbare_map() -> void:
	var tmp := _tmp()
	_write(tmp.path_join("app/Velvet Table.exe"), OLD_BYTES)
	var tr := FileTransport.new()
	tr.routes["https://fake.invalid/api"] = {"offline": true}
	var r := Updater.run(tr, _cfg(tmp, "https://fake.invalid/api"))
	assert_eq(r["state"], "offline", "geen internet: gewoon starten")
	# exe-map bestaat niet/onbeschrijfbaar: niets forceren
	var tr2 := FileTransport.new()
	tr2.routes["https://fake.invalid/api"] = {"text": JSON.stringify(_release("v0.2.0", ["VelvetTable-0.2.0-windows-x64.zip"]))}
	var cfg := _cfg(tmp, "https://fake.invalid/api")
	cfg["exe_path"] = tmp.path_join("bestaat-niet/Velvet Table.exe")
	var r2 := Updater.run(tr2, cfg)
	assert_eq(r2["state"], "error")
	assert_true(str(r2["message"]).contains("niet beschrijfbaar"), r2["message"])
	assert_eq(tr2.requested.size(), 1, "niets gedownload")
	_rm(tmp)

func _staged(tmp: String) -> Dictionary:
	var cfg := _cfg(tmp, "")
	_write(cfg["exe_path"], OLD_BYTES)
	_write(tmp.path_join("nieuw.exe"), NEW_BYTES)
	DirAccess.make_dir_recursive_absolute(str(cfg["cache_dir"]).get_base_dir())
	assert_true(Updater.place_ready(tmp.path_join("nieuw.exe"), cfg, "0.2.0")["ok"])
	return cfg

func test_klaarstaande_update_bij_de_volgende_start() -> void:
	var tmp := _tmp()
	var cfg := _staged(tmp)
	var exe: String = cfg["exe_path"]
	assert_eq(FileAccess.get_file_as_string(exe), OLD_BYTES, "klaarzetten raakt de exe niet aan")
	var r := Updater.apply_ready(cfg, true)
	assert_eq([r["state"], r["version"]], ["installed", "0.2.0"])
	assert_eq([FileAccess.get_file_as_string(exe), FileAccess.get_file_as_string(exe + ".old")], [NEW_BYTES, OLD_BYTES])
	assert_eq(Updater.apply_ready(cfg, true)["state"], "none", "geen tweede keer: geen herstartlus")
	_rm(tmp)
	# beschadigd, van een andere exe, niet nieuwer, of onleesbaar: nooit plaatsen
	for k in 4:
		tmp = _tmp()
		cfg = _staged(tmp)
		exe = cfg["exe_path"]
		match k:
			0: _write(Updater.new_path(exe), NEW_BYTES.left(9))
			1: cfg["exe_path"] = tmp.path_join("app/Ander.exe")
			2: cfg["current_version"] = "0.2.0"
			3: _write(Updater.ready_file(cfg["cache_dir"]), "{half")
		r = Updater.apply_ready(cfg, true)
		assert_eq([r["state"], r["code"]], ["error", "checksum_mismatch"] if k == 0 else ["none", ""], "geval %d" % k)
		assert_eq(FileAccess.get_file_as_string(exe), OLD_BYTES, "oude exe ongemoeid, geval %d" % k)
		if k == 0:
			assert_true(Updater.read_ready(cfg).is_empty() and not FileAccess.file_exists(Updater.new_path(exe)), "weggegooid")
		_rm(tmp)

## Plaatsen lukt niet: de oude exe blijft, de pogingen worden geteld (een start stopt na READY_TRIES), later kan het alsnog.
func test_wissel_mislukt_laat_oude_exe_staan() -> void:
	var tmp := _tmp()
	var cfg := _staged(tmp)
	var exe: String = cfg["exe_path"]
	DirAccess.make_dir_recursive_absolute(exe + ".old")
	for k in 2:
		var r := Updater.apply_ready(cfg, true)
		assert_eq([r["state"], r["code"]], ["error", "replace"])
		assert_eq(FileAccess.get_file_as_string(exe), OLD_BYTES)
	assert_eq(int(Updater.read_ready(cfg)["tries"]), 2)
	DirAccess.remove_absolute(exe + ".old")
	assert_eq(Updater.apply_ready(cfg, true)["state"], "installed")
	_rm(tmp)

## Staat dezelfde versie al klaar, dan niet opnieuw downloaden.
func test_klaarstaande_versie_niet_opnieuw_downloaden() -> void:
	var tmp := _tmp()
	var cfg := _staged(tmp)
	var tr := FileTransport.new()
	var r := Updater.install(tr, cfg, {"version": "0.2.0", "name": WIN, "url": "x", "checksums_url": "y"})
	assert_eq([r["state"], tr.requested.size()], ["ready", 0])
	_rm(tmp)

func test_swap_exe_herstelt_bij_fout() -> void:
	var tmp := _tmp()
	var exe := tmp.path_join("Velvet Table.exe")
	_write(exe, OLD_BYTES)
	var r := Updater.swap_exe(exe)      # er staat niets klaar
	assert_true(not r["ok"])
	assert_eq(FileAccess.get_file_as_string(exe), OLD_BYTES, "oude exe teruggezet")
	assert_true(not FileAccess.file_exists(exe + ".old"))
	_rm(tmp)

# ------------------------------------------------------------------ de lijst (checksums.txt) als eerste weg

const LIST := "https://fake.invalid/latest/checksums.txt"
const BASE := "https://fake.invalid/download"
const API := "https://fake.invalid/api"
const WIN := "VelvetTable-0.2.0-windows-x64.zip"
const LIN := "VelvetTable-0.2.0-linux-x64.tar.gz"

func _list_cfg(tmp: String) -> Dictionary:
	var c := _cfg(tmp, API)
	c["list_url"] = LIST
	c["download_base"] = BASE
	return c

func _list(names: Array) -> Dictionary:
	var s := ""
	for n in names:
		s += "%s  %s\n" % ["a".repeat(64), n]
	return {"text": s}

func test_pakketnaam_lezen() -> void:
	assert_eq(Updater.parse_package_name(WIN), {"version": "0.2.0", "key": "windows-x64"})
	assert_eq(Updater.parse_package_name(LIN), {"version": "0.2.0", "key": "linux-x64"})
	assert_eq(Updater.parse_package_name("VelvetTable-1.0.0-beta.2-windows-x64.zip")["version"], "1.0.0-beta.2")
	for n in ["twofly.json", "VelvetTable-0.2-windows-x64.zip", "VelvetTable-0.2.0-windows-x64.tar.gz", "VelvetTable-0.2.0-windows-x64.zip.exe",
			"VelvetTable-0.2.0/../x-windows-x64.zip", "xVelvetTable-0.2.0-windows-x64.zip"]:
		assert_true(Updater.parse_package_name(n).is_empty(), n)

## De echte lijst van v0.5.2: zolang die vorm blijft, vinden uitgebrachte versies hun updates.
func test_vorm_van_uitgebrachte_lijst() -> void:
	var txt := "5538e9b2b51270c0150aaa8e49753282e1e7a0fbcbae90f38ab68c011eababc5  VelvetTable-0.5.2-windows-x64.zip\n" \
		+ "e8bc3bc77c5793192d997c33d738d7ff1d506e256c1f09e3dfa2a79486f130ea  VelvetTable-0.5.2-linux-x64.tar.gz\n" \
		+ "a249aac20c800817b98dd3bb9e32e3453fbc87fb94590bb70dfb411281e4fffb  twofly.json\n"
	var base := "https://github.com/patatties/velvet-table-online/releases/download"
	assert_eq(Updater.DOWNLOAD_BASE, base)
	var w := Updater.pick_from_list(txt, "windows-x64", base)
	assert_eq(w["version"], "0.5.2")
	assert_eq(w["url"], base + "/v0.5.2/VelvetTable-0.5.2-windows-x64.zip")
	assert_eq(w["checksums_url"], base + "/v0.5.2/checksums.txt", "uit de vaste map, niet uit latest")
	assert_eq(Updater.pick_from_list(txt, "linux-x64", base)["name"], "VelvetTable-0.5.2-linux-x64.tar.gz")

func test_lijst_nieuwer_gelijk_en_geen_pakket() -> void:
	var tr := FileTransport.new()
	var cfg := _list_cfg("C:/bestaat-niet")
	tr.routes[LIST] = _list([WIN, LIN, "twofly.json"])
	var r := Updater.check(tr, cfg)
	assert_eq(r["state"], "available", str(r["log"]))
	assert_eq(r["version"], "0.2.0")
	assert_eq(r["pick"]["url"], BASE + "/v0.2.0/" + WIN)
	for cur in ["0.2.0", "0.3.0"]:
		cfg["current_version"] = cur
		r = Updater.check(tr, cfg)
		assert_eq(r["state"], "uptodate", cur)
		assert_eq(r["version"], cur)
	assert_eq(tr.requested, [LIST, LIST, LIST], "de API wordt niet gevraagd")
	cfg["current_version"] = "0.1.0"
	tr.routes[LIST] = _list([LIN])
	r = Updater.check(tr, cfg)
	assert_eq(r["state"], "error")
	assert_eq(r["code"], "no_package")
	assert_true(r["pick"].is_empty())

func test_ene_weg_dicht_andere_werkt() -> void:
	var tr := FileTransport.new()
	var cfg := _list_cfg("C:/bestaat-niet")
	tr.routes[API] = {"status": 403, "retry_s": 600}
	tr.routes[LIST] = _list([WIN])
	assert_eq(Updater.check(tr, cfg)["state"], "available", "API-limiet op: de lijst werkt gewoon")
	tr.routes[API] = {"text": JSON.stringify(_release("v0.2.0", [WIN]))}
	for bad in [{"status": 403}, {"status": 404}, {"offline": true}, {"text": "<html>geen lijst</html>"}, _list(["twofly.json"]),
			_list([WIN, "VelvetTable-0.3.0-linux-x64.tar.gz"])]:
		tr.routes[LIST] = bad
		var r := Updater.check(tr, cfg)
		assert_eq(r["state"], "available", "terugval op de API bij " + str(bad))
		assert_eq(r["pick"]["checksums_url"], "https://fake.invalid/dl/checksums.txt")

func test_beide_wegen_mislukt() -> void:
	var tr := FileTransport.new()
	var cfg := _list_cfg("C:/bestaat-niet")
	# [lijst, api, state, code, http, retry_min]
	for c in [
			[{"offline": true}, {"offline": true}, "offline", "offline", 0, 0],
			[{"status": 429}, {"status": 403, "retry_s": 61}, "error", "busy", 403, 2],
			[{"offline": true}, {"status": 403}, "error", "busy", 403, 0],
			[{"status": 503}, {"status": 403, "retry_s": 60}, "error", "busy", 403, 1],
			[{"status": 503}, {"offline": true}, "error", "server", 503, 0],
			[{"text": "rommel"}, {"text": "[]"}, "error", "bad_reply", 0, 0],
			[{"text": "rommel"}, {"text": "{\"message\": \"x\"}"}, "error", "bad_reply", 0, 0]]:
		tr.routes[LIST] = c[0]
		tr.routes[API] = c[1]
		var r := Updater.check(tr, cfg)
		assert_eq([r["state"], r["code"], r["http"], r["retry_min"]], c.slice(2), str(c))
		if c[4] > 0:
			assert_true(str(r["log"]).contains(str(c[4])), "statuscode in het log: " + str(r["log"]))

func test_lijst_installeren_met_vaste_release() -> void:
	var tmp := _tmp()
	_write(tmp.path_join("app/Velvet Table.exe"), OLD_BYTES)
	var zip := tmp.path_join("srv/" + WIN)
	DirAccess.make_dir_recursive_absolute(zip.get_base_dir())
	_make_zip(zip)
	var good := {"text": "%s  %s\n" % [FileAccess.get_sha256(zip), WIN]}
	var tr := FileTransport.new()
	var cfg := _list_cfg(tmp)
	tr.routes[LIST] = good
	tr.routes[BASE + "/v0.2.0/" + WIN] = {"file": zip}
	# de vaste map beslist over de hash, ook als "latest" iets anders zegt
	for c in [[{"text": "%s  %s\n" % ["0".repeat(64), WIN]}, "checksum_mismatch"], [_list([LIN]), "no_checksum"],
			[{"status": 404}, "checksums"], [{"status": 429}, "busy"]]:
		tr.routes[BASE + "/v0.2.0/checksums.txt"] = c[0]
		var bad := Updater.run(tr, cfg)
		assert_eq([bad["state"], bad["code"]], ["error", c[1]])
		assert_eq(FileAccess.get_file_as_string(cfg["exe_path"]), OLD_BYTES, "oude exe ongemoeid bij " + c[1])
	# intussen komt 0.3.0 uit: latest wijst ernaar, maar de gekozen 0.2.0 blijft kloppen
	tr.routes[BASE + "/v0.2.0/checksums.txt"] = good
	var chk := Updater.check(tr, cfg)
	tr.routes[LIST] = _list(["VelvetTable-0.3.0-windows-x64.zip"])
	var r := Updater.install(tr, cfg, chk["pick"])
	assert_eq(r["state"], "ready", str(r["log"]))
	assert_eq(FileAccess.get_file_as_string(Updater.new_path(cfg["exe_path"])), NEW_BYTES)
	_rm(tmp)

func test_alleen_github_hosts() -> void:
	for h in ["github.com", "api.github.com", "release-assets.githubusercontent.com", "GitHub.com"]:
		assert_true(HttpTransport.is_github_host(h), h)
	for h in ["evil.com", "github.com.evil.com", "evilgithub.com", "githubusercontent.com.evil.com", "xgithubusercontent.com",
			"github.com@evil.com", "evil.com?x.githubusercontent.com", "evil.com#.githubusercontent.com", ""]:
		assert_true(not HttpTransport.is_github_host(h), h)
	var gh := HttpTransport.parse_url("https://github.com/a")
	assert_eq(HttpTransport.refuse_reason(HttpTransport.parse_url("https://release-assets.githubusercontent.com/x"), gh), "")
	for u in ["http://github.com/a", "https://evil.com/a", "http://127.0.0.1/a", "https://localhost/a", "ftp://github.com/a"]:
		assert_true(HttpTransport.refuse_reason(HttpTransport.parse_url(u), gh) != "", "redirect geweigerd: " + u)
	assert_true(HttpTransport.new().get_text("https://evil.com/a", 1.0)["error"].contains("host niet toegestaan"))

func test_wachttijd_uit_headers() -> void:
	assert_eq(HttpTransport.retry_seconds({"Retry-After": "120"}, 1000), 120)
	assert_eq(HttpTransport.retry_seconds({"X-RateLimit-Remaining": "0", "X-RateLimit-Reset": "1600"}, 1000), 600)
	assert_eq(HttpTransport.retry_seconds({"x-ratelimit-remaining": "5", "x-ratelimit-reset": "1600"}, 1000), 0, "limiet niet op")
	assert_eq(HttpTransport.retry_seconds({"x-ratelimit-remaining": "0", "x-ratelimit-reset": "900"}, 1000), 0, "klok loopt voor: onbekend")
	assert_eq(HttpTransport.retry_seconds({"Retry-After": "Wed, 16 Dec 2026"}, 1000), 0)
	assert_eq(HttpTransport.retry_seconds({}, 1000), 0)

# ------------------------------------------------------------------ lokale HTTP-server

var _srv_thread: Thread
var _srv_stop := false
var _srv_files: Dictionary = {}     # pad -> PackedByteArray
var _srv_hits: Array = []
var _srv_mutex := Mutex.new()

func _srv_run(server: TCPServer) -> void:
	while not _srv_stop:
		if server.is_connection_available():
			var c := server.take_connection()
			var req := ""
			var t0 := Time.get_ticks_msec()
			while not req.contains("\r\n\r\n") and Time.get_ticks_msec() - t0 < 2000:
				c.poll()
				var n := c.get_available_bytes()
				if n > 0:
					req += c.get_string(n)
				else:
					OS.delay_msec(1)
			var path := req.split(" ")[1] if req.split(" ").size() > 1 else "/"
			_srv_mutex.lock()
			_srv_hits.append(path)
			_srv_mutex.unlock()
			var head := "HTTP/1.1 200 OK"
			var body := PackedByteArray()
			var extra := ""
			if path.begins_with("/dl/"):
				head = "HTTP/1.1 302 Found"
				extra = "Location: /files/%s\r\n" % path.substr(4)
			elif path == "/limiet":
				head = "HTTP/1.1 403 Forbidden"
				extra = "Retry-After: 90\r\n"
			elif path == "/weg":
				head = "HTTP/1.1 302 Found"
				extra = "Location: https://evil.com/x\r\n"
			elif _srv_files.has(path):
				body = _srv_files[path]
			else:
				head = "HTTP/1.1 404 Not Found"
			var resp := (head + "\r\n" + extra + "Content-Length: %d\r\nConnection: close\r\n\r\n" % body.size()).to_utf8_buffer()
			resp.append_array(body)
			c.put_data(resp)
			OS.delay_msec(5)
			c.disconnect_from_host()
		else:
			OS.delay_msec(1)

func _srv_start() -> int:
	var server := TCPServer.new()
	var port := 0
	for p in range(47890, 47990):
		if server.listen(p, "127.0.0.1") == OK:
			port = p
			break
	assert_true(port != 0, "vrije poort voor de testserver")
	_srv_stop = false
	_srv_thread = Thread.new()
	_srv_thread.start(_srv_run.bind(server))
	return port

func _srv_end() -> void:
	_srv_stop = true
	_srv_thread.wait_to_finish()

func test_end_to_end_via_lokale_http_server() -> void:
	var tmp := _tmp()
	_write(tmp.path_join("app/Velvet Table.exe"), OLD_BYTES)
	var zip := tmp.path_join("srv/VelvetTable-0.3.3-windows-x64.zip")
	DirAccess.make_dir_recursive_absolute(zip.get_base_dir())
	_make_zip(zip)
	var port := _srv_start()
	var base := "http://127.0.0.1:%d" % port
	var rel := {"tag_name": "v0.3.3", "assets": [
		{"name": "VelvetTable-0.3.3-windows-x64.zip", "browser_download_url": base + "/dl/VelvetTable-0.3.3-windows-x64.zip", "size": 1},
		{"name": "checksums.txt", "browser_download_url": base + "/checksums.txt", "size": 1}]}
	_srv_files["/api/latest"] = JSON.stringify(rel).to_utf8_buffer()
	_srv_files["/checksums.txt"] = ("%s  VelvetTable-0.3.3-windows-x64.zip\n" % FileAccess.get_sha256(zip)).to_utf8_buffer()
	_srv_files["/files/VelvetTable-0.3.3-windows-x64.zip"] = FileAccess.get_file_as_bytes(zip)
	var cfg := _cfg(tmp, base + "/api/latest")
	cfg["list_url"] = base + "/limiet"
	cfg["download_base"] = base
	var lim := HttpTransport.new().get_text(base + "/limiet", 3.0)
	var weg := HttpTransport.new().get_text(base + "/weg", 3.0)
	var r := Updater.run(HttpTransport.new(), cfg)
	_srv_end()
	assert_eq([lim["ok"], lim["code"], lim["retry_s"]], [false, 403, 90])
	assert_true(not weg["ok"] and str(weg["error"]).contains("host niet toegestaan"), "redirect naar buiten geweigerd: " + str(weg))
	assert_eq(r["state"], "ready", str(r["log"]))
	assert_eq(FileAccess.get_file_as_string(Updater.new_path(cfg["exe_path"])), NEW_BYTES)
	assert_true(_srv_hits.has("/files/VelvetTable-0.3.3-windows-x64.zip"), "asset via redirect opgehaald: " + str(_srv_hits))
	_rm(tmp)

func test_http_transport_offline_en_time_out() -> void:
	var t := HttpTransport.new()
	var t0 := Time.get_ticks_msec()
	var r := t.get_text("http://127.0.0.1:1/api", 1.0)
	assert_true(not r["ok"], "niets luistert op poort 1")
	assert_true(Time.get_ticks_msec() - t0 < 3500, "geeft snel op")
	assert_true(not t.get_text("http://voorbeeld.example/api", 1.0)["ok"], "gewone http naar buiten geweigerd")
	assert_true(str(t.get_text("http://voorbeeld.example/api", 1.0)["error"]).contains("https"))
	assert_eq(HttpTransport.parse_url("https://api.github.com/repos/x")["port"], 443)
	assert_eq(HttpTransport.parse_url("http://127.0.0.1:8080/a?b=1")["path"], "/a?b=1")
	assert_eq(HttpTransport.resolve_location(HttpTransport.parse_url("https://a.b/x/y"), "/z"), "https://a.b:443/z")

func test_cleanup_ruimt_ook_reservenamen_op() -> void:
	var tmp := _tmp()
	var exe := tmp.path_join("Velvet Table.exe")
	_write(exe, OLD_BYTES)
	_write(exe + ".old", OLD_BYTES)
	_write(exe + ".old.1", OLD_BYTES)
	_write(exe + ".old.notes", "blijft")      # geen reservenaam: niet aanraken
	assert_eq(Updater.old_files(exe).size(), 2, "twee oude exe's gevonden")
	assert_true(Updater.cleanup_old(exe), "alles opgeruimd")
	assert_true(not FileAccess.file_exists(exe + ".old") and not FileAccess.file_exists(exe + ".old.1"))
	assert_true(FileAccess.file_exists(exe + ".old.notes") and FileAccess.file_exists(exe), "andere bestanden blijven")
	assert_true(Updater.cleanup_old(exe), "niets meer te doen is ook goed")
	_rm(tmp)

func test_vergrendelde_old() -> void:
	var tmp := _tmp()
	var exe := tmp.path_join("Velvet Table.exe")
	var nieuw := tmp.path_join("nieuw.exe")
	_write(exe, OLD_BYTES)
	_write(nieuw, NEW_BYTES)
	_write(exe + ".old", "VORIGE")
	# de .old is nog open (vorig proces): opruimen lukt nu niet, maar later wel (UpdateManager probeert opnieuw)
	var lock := FileAccess.open(exe + ".old", FileAccess.READ)
	var locked := FileAccess.file_exists(exe + ".old") and DirAccess.remove_absolute(exe + ".old") != OK
	if locked:
		assert_true(not Updater.cleanup_old(exe), "vergrendeld: nog niet opgeruimd")
		DirAccess.copy_absolute(nieuw, Updater.new_path(exe))
		var r := Updater.swap_exe(exe)
		assert_true(not r["ok"], "niet hernoembaar en niet verwijderbaar: update niet toegepast")
		assert_eq(FileAccess.get_file_as_string(exe), OLD_BYTES, "huidige exe blijft intact")
	lock = null
	assert_true(Updater.cleanup_old(exe), "na het loslaten opgeruimd")
	assert_eq(Updater.old_files(exe).size(), 0)
	# een opzij gezette .old.<n> (hernoemd omdat hij vastzat) gaat bij de volgende poging ook weg
	_write(exe + ".old.3", "VORIGE")
	DirAccess.copy_absolute(nieuw, Updater.new_path(exe))
	var r2 := Updater.swap_exe(exe)
	assert_true(r2["ok"], str(r2))
	assert_true(Updater.cleanup_old(exe))
	assert_eq(Updater.old_files(exe).size(), 0, "ook .old en .old.3 weg")
	_rm(tmp)
